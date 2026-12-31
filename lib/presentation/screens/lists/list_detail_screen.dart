import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/failure.dart';
import '../../../core/languages.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../../domain/entities/word_variant.dart';
import '../../../domain/repositories/vocabulary_repository.dart';
import '../../navigation/shell_route_visibility.dart';
import '../../navigation/share_origin.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/purchases/purchase_provider.dart'
    show subscriptionsEnabledProvider;
import '../../widgets/scroll_affordance.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/pond_words.dart';
import '../../providers/lists/vocab_assistant_provider.dart';
import '../../../data/datasources/remote/vocab_assistant_datasource.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../providers/quiz/quiz_provider.dart';
import '../quiz/prepare_session_screen.dart' show prepareSessionLocation;
import 'list_dialogs.dart';
import 'list_study_button.dart';

/// A list (docs/design/charte-etang.md): its words with their state, one button
/// that studies them, and an edit mode to rename the list, change, remove and
/// move its words, or delete it.
class ListDetailScreen extends ConsumerStatefulWidget {
  const ListDetailScreen({super.key, required this.listId});
  final String listId;

  @override
  ConsumerState<ListDetailScreen> createState() => _ListDetailScreenState();
}

class _ListDetailScreenState extends ConsumerState<ListDetailScreen> {
  bool _editMode = false;

  /// The order just given to the words, shown before it is saved.
  List<String>? _order;

  /// The list was deleted from here: the screen has nothing left to show.
  bool _deleted = false;

  /// One focus node for each word moved, so that the focus follows it.
  final _handles = <String, FocusNode>{};

  @override
  void dispose() {
    for (final node in _handles.values) {
      node.dispose();
    }
    super.dispose();
  }

  VocabularyList? _confirmedList(AsyncValue<VocabularyList?> info) =>
      info.isLoading ? null : info.asData?.value;

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/lists');
    }
  }

  @override
  Widget build(BuildContext context) => PondWater(
    child: WhenRouteCurrent(
      onCurrent: _deleted ? _leave : null,
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenListDetail),
        backgroundColor: Colors.transparent,
        body: SafeArea(child: _deleted ? const SizedBox() : _page(context)),
      ),
    ),
  );

  Widget _page(BuildContext context) {
    final infoProvider = listInfoProvider(widget.listId);
    final listAsync = ref.watch(infoProvider);
    final list = _confirmedList(listAsync);
    final wordsAsync = ref.watch(listWordsProvider(widget.listId));
    final knownAsync = ref.watch(knownConceptsProvider(widget.listId));
    // The known words may fail: the words are shown without their state.
    final loading =
        listAsync.isLoading ||
        (list != null && (wordsAsync.isLoading || knownAsync.isLoading));
    final words = loading || list == null || wordsAsync.hasError
        ? null
        : _ordered(wordsAsync.requireValue);
    final known = knownAsync.hasError ? null : knownAsync.valueOrNull;
    final knownCount = words == null || known == null
        ? null
        : words.where((word) => known.contains(word.concept.id)).length;
    final total = words?.length ?? 0;
    final onWater = PondPalette.of(context).onWater;

    final Widget? action = switch (list) {
      null => null,
      final list when _editMode => PondOutlineButton(
        key: const ValueKey(WidgetKeys.listDetailDelete),
        label: 'list_detail.delete_list'.tr(),
        icon: Icons.delete_outline_rounded,
        color: onWater,
        onPressed: () => _deleteList(context, list),
      ),
      final list when total > 0 => ListStudyButton(
        list: list,
        known: knownCount,
        total: total,
      ),
      _ => null,
    };

    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    return Column(
      children: [
        _topBar(context, list),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // The button stays in reach, unless it would hide the words.
              final pinned =
                  constraints.maxHeight >=
                  400 * MediaQuery.textScalerOf(context).scale(16) / 16;
              final page = ScrollAffordance.slivers(
                hint: 'v3.scroll_hint'.tr(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                slivers: [
                  box(
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: HangulText(
                              listAsync.valueOrNull?.name ??
                                  'list_detail.appbar_fallback'.tr(),
                              style: nameHeadline(context),
                              color: onWater,
                            ),
                          ),
                          if (total > 0)
                            Text(
                              [
                                wordCountLabel(total),
                                if (knownCount != null)
                                  knownAndToStudy(knownCount, total),
                              ].join(' · '),
                              style: PondText.body.copyWith(color: onWater),
                            ),
                          if (words == null)
                            PondReading(
                              loading: loading,
                              message:
                                  (loading
                                          ? 'v3.lists_loading'
                                          : 'common.error')
                                      .tr(),
                              onRetry: () => ref
                                ..invalidate(infoProvider)
                                ..invalidate(listWordsProvider(widget.listId)),
                              onWater: true,
                            )
                          else if (_editMode)
                            PondLink(
                              key: const ValueKey(WidgetKeys.listDetailRename),
                              label: 'lists.rename_dialog_title'.tr(),
                              onPressed: () =>
                                  showRenameListDialog(context, ref, list!),
                              onWater: true,
                            ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  if (words != null && words.isEmpty)
                    box(
                      _EmptyState(onAddTap: () => _showAddWordDialog(context)),
                    ),
                  if (words != null && words.isNotEmpty)
                    _wordsCard(context, list!, words, known),
                  if (!pinned && action != null) ...[
                    box(const SizedBox(height: 16)),
                    box(action),
                  ],
                ],
              );
              if (!pinned || action == null) return page;
              return Column(
                children: [
                  Expanded(child: page),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: action,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _topBar(BuildContext context, VocabularyList? list) {
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          PondTouch(
            child: IconButton(
              key: const ValueKey(WidgetKeys.listDetailBack),
              tooltip: 'common.back'.tr(),
              color: onWater,
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: _leave,
            ),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: list == null
                  ? null
                  : PondLink(
                      key: const ValueKey(WidgetKeys.listDetailEdit),
                      label:
                          (_editMode
                                  ? 'list_detail.action_done'
                                  : 'list_detail.action_edit')
                              .tr(),
                      onPressed: () => setState(() {
                        _editMode = !_editMode;
                        _order = null;
                      }),
                      onWater: true,
                    ),
            ),
          ),
          if (list != null && !_editMode) _menu(context, list),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context, VocabularyList list) {
    // AI suggestions and share links need the account server: V1 offers none
    // (V1-06).
    final accounts = ref.watch(accountsEnabledProvider);
    PopupMenuItem<VoidCallback> item(
      String key,
      IconData icon,
      String label,
      VoidCallback onTap,
    ) => PopupMenuItem(
      key: ValueKey(key),
      value: onTap,
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          // Flexible: the menu caps its width, and a long label wraps.
          Flexible(child: Text(label.tr())),
        ],
      ),
    );
    return Theme(
      data: pondPaperTheme(context),
      child: Builder(
        builder: (trigger) => PondTouch(
          child: PopupMenuButton<VoidCallback>(
            key: const ValueKey(WidgetKeys.listDetailMenu),
            icon: Icon(
              Icons.more_vert_rounded,
              color: PondPalette.of(context).onWater,
            ),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              item(
                WidgetKeys.listDetailConfigure,
                Icons.tune_rounded,
                'quiz_setup.title',
                () => context.push(
                  prepareSessionLocation(
                    (list.langA, list.langB),
                    source: (source: QuizSource.list, listId: list.id),
                  ),
                ),
              ),
              item(
                WidgetKeys.listDetailHandsFree,
                Icons.headset_mic_rounded,
                'quiz_setup.mode_hands_free_label',
                () => context.push(
                  '/quiz',
                  extra: QuizArgs(
                    listId: list.id,
                    source: QuizSource.list,
                    mode: QuizMode.handsFree,
                    direction: QuizDirectionChoice.both,
                    cardLimit: 10,
                    langA: list.langA,
                    langB: list.langB,
                  ),
                ),
              ),
              item(
                WidgetKeys.listDetailExport,
                Icons.ios_share_outlined,
                'list_detail.menu_export',
                () => _exportList(trigger, list.name),
              ),
              if (accounts) ...[
                item(
                  WidgetKeys.listDetailShareLink,
                  Icons.link_rounded,
                  'lists.menu_share_link',
                  () => _shareLink(trigger, list.name),
                ),
                item(
                  WidgetKeys.listDetailAiSuggestItem,
                  Icons.auto_awesome_rounded,
                  'list_detail.menu_ai_suggest',
                  () => _showAiSuggestionsSheet(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The words on one card. Only the rows on screen are built: a list may hold
  /// a thousand words.
  Widget _wordsCard(
    BuildContext context,
    VocabularyList list,
    List<ListWord> words,
    Set<String>? known,
  ) {
    Widget row(BuildContext context, int index) {
      final word = words[index];
      return _WordTile(
        key: ValueKey(word.concept.id),
        word: word,
        list: list,
        known: known?.contains(word.concept.id),
        first: index == 0,
        onEdit: _editMode ? (a, b) => _showEditWordDialog(context, a, b) : null,
        handle: _editMode ? (name) => _handle(name, words, index) : null,
      );
    }

    // The menu of a handle, opened from the card, is of paper too.
    return Theme(
      data: pondPaperTheme(context),
      child: DecoratedSliver(
        decoration: pondPaper(PondPalette.of(context).paper),
        sliver: SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: PondLink(
                        key: const ValueKey(WidgetKeys.listDetailAddWord),
                        label: 'list_detail.add_word_bar'.tr(),
                        onPressed: () => _showAddWordDialog(context),
                      ),
                    ),
                  ),
                ),
              ),
              if (_editMode)
                SliverReorderableList(
                  itemCount: words.length,
                  itemBuilder: row,
                  onReorderItem: (from, to) => _move(words, from, to),
                  proxyDecorator: (child, _, _) => DecoratedBox(
                    decoration: pondPaper(PondPalette.of(context).paper),
                    child: child,
                  ),
                )
              else
                SliverList.builder(itemCount: words.length, itemBuilder: row),
            ],
          ),
        ),
      ),
    );
  }

  /// Moves a word: dragged, or touched to choose where it goes.
  Widget _handle(String name, List<ListWord> words, int index) =>
      ReorderableDragStartListener(
        index: index,
        child: Builder(
          builder: (button) => IconButton(
            key: ValueKey(WidgetKeys.conceptMoveIcon(name)),
            focusNode: _handles[words[index].concept.id] ??= FocusNode(),
            tooltip: 'list_detail.move_word_action'.tr(
              namedArgs: {
                'word': name,
                'n': '${index + 1}',
                'total': '${words.length}',
              },
            ),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(48),
              visualDensity: VisualDensity.standard,
              foregroundColor: PondPalette.inkSecondary,
            ),
            onPressed: words.length < 2
                ? null
                : () => _choosePlace(button, words, index),
            icon: const Icon(Icons.drag_indicator_rounded, size: 20),
          ),
        ),
      );

  Future<void> _choosePlace(
    BuildContext button,
    List<ListWord> words,
    int index,
  ) async {
    final texts = WidgetsLocalizations.of(context);
    final last = words.length - 1;
    final box = button.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    PopupMenuItem<int> item(int place, String label) =>
        PopupMenuItem(value: place, child: Text(label));
    final to = await showMenu<int>(
      context: button,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
        Offset.zero & overlay.size,
      ),
      items: [
        if (index > 0) ...[
          item(index - 1, texts.reorderItemUp),
          item(0, texts.reorderItemToStart),
        ],
        if (index < last) ...[
          item(index + 1, texts.reorderItemDown),
          item(last, texts.reorderItemToEnd),
        ],
      ],
    );
    if (to == null || !mounted) return;
    final node = _handles[words[index].concept.id];
    unawaited(_move(words, index, to));
    WidgetsBinding.instance.addPostFrameCallback((_) => node?.requestFocus());
  }

  /// [words] in the order just given; a word added since goes last.
  List<ListWord> _ordered(List<ListWord> words) {
    final order = _order;
    if (order == null) return words;
    final byId = {for (final word in words) word.concept.id: word};
    return [for (final id in order) ?byId.remove(id), ...byId.values];
  }

  Future<void> _move(List<ListWord> words, int from, int to) async {
    if (from == to) return;
    final order = [for (final word in words) word.concept.id];
    order.insert(to, order.removeAt(from));
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _order = order);
    final result = await ref
        .read(listActionsProvider.notifier)
        .reorderWords(widget.listId, order);
    if (!mounted || result.isSuccess) return;
    // A later move has its own answer; "Done" keeps no order to put back.
    if (_order != null && !identical(_order, order)) return;
    setState(() => _order = null);
    messenger.showSnackBar(SnackBar(content: Text('common.save_failed'.tr())));
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _exportList(BuildContext context, String listName) async {
    final listId = widget.listId;
    final repository = ref.read(vocabularyRepositoryProvider);
    final token = ref.read(authSessionIdentityProvider).token;
    final origin = captureShareOrigin(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref
        .read(listActionsProvider.notifier)
        .exportList(
          listId,
          listName.isEmpty ? listId : listName,
          shareOrigin: () =>
              _isCurrentForm(listId, repository, token) ? origin() : null,
        );
    if (error != null &&
        _isCurrentForm(listId, repository, token) &&
        origin() != null) {
      messenger.showSnackBar(SnackBar(content: Text('common.error'.tr())));
    }
  }

  Future<void> _shareLink(BuildContext context, String listName) async {
    final listId = widget.listId;
    final isCurrent = captureListSession(context, ref);
    final origin = captureShareOrigin(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(listActionsProvider.notifier)
        .generateAndShareLink(listId, listName, shareOrigin: origin);
    if (result.isFailure && isCurrent() && origin() != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.exceptionOrNull is NetworkException
                ? 'auth.error_network'.tr()
                : 'lists.share_link_error_fallback'.tr(),
          ),
        ),
      );
    }
  }

  Future<void> _deleteList(BuildContext context, VocabularyList list) async {
    final isCurrent = captureListSession(context, ref);
    final actions = ref.read(listActionsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDeleteList(context, list.name) || !isCurrent()) return;
    final result = await actions.deleteList(list.id);
    if (!mounted) return;
    if (result.isSuccess) {
      setState(() => _deleted = true);
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text('common.delete_failed'.tr())),
      );
    }
  }

  bool _isCurrentForm(
    String listId,
    VocabularyRepository repository,
    Object sessionToken,
  ) =>
      mounted &&
      widget.listId == listId &&
      identical(ref.read(authSessionIdentityProvider).token, sessionToken) &&
      identical(ref.read(vocabularyRepositoryProvider), repository);

  bool _canSuggest(
    String listId,
    VocabularyList list,
    VocabularyRepository repository,
    Object sessionToken,
  ) {
    if (!_isCurrentForm(listId, repository, sessionToken)) {
      return false;
    }
    final latest = _confirmedList(ref.read(listInfoProvider(listId)));
    return (latest?.langA, latest?.langB) == (list.langA, list.langB);
  }

  Future<void> _showAddWordDialog(BuildContext context) async {
    final listId = widget.listId;
    final list = _confirmedList(ref.read(listInfoProvider(listId)));
    if (list == null) return;
    final repository = ref.read(vocabularyRepositoryProvider);
    final sessionToken = ref.read(authSessionIdentityProvider).token;

    final failure = await showPondDialog<AppException>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _WordPairDialog(
        listId: listId,
        langA: list.langA,
        langB: list.langB,
        // No AI translation without accounts (V1-06): the dialog hides it.
        canTranslate: ref.read(accountsEnabledProvider)
            ? () => _canSuggest(listId, list, repository, sessionToken)
            : null,
        onSubmit: (wordA, wordB) async {
          if (!_isCurrentForm(listId, repository, sessionToken)) {
            return const PermissionException();
          }
          final result = await ref
              .read(listActionsProvider.notifier)
              .addConcept(
                listId: listId,
                wordA: wordA,
                wordB: wordB,
                expectedPair: (list.langA, list.langB),
              );
          return result.exceptionOrNull;
        },
      ),
    );

    if (failure is QuotaExceededException &&
        context.mounted &&
        _isCurrentForm(listId, repository, sessionToken) &&
        ref.read(subscriptionsEnabledProvider)) {
      context.push('/paywall');
    }
  }

  Future<void> _showEditWordDialog(
    BuildContext context,
    WordVariant variantA,
    WordVariant variantB,
  ) async {
    final listId = widget.listId;
    final list = _confirmedList(ref.read(listInfoProvider(listId)));
    if (list == null ||
        (list.langA, list.langB) != (variantA.langCode, variantB.langCode)) {
      return;
    }
    final repository = ref.read(vocabularyRepositoryProvider);
    final sessionToken = ref.read(authSessionIdentityProvider).token;
    await showPondDialog<AppException>(
      context: context,
      builder: (ctx) => _WordPairDialog(
        listId: listId,
        langA: list.langA,
        langB: list.langB,
        originalWords: (variantA.word, variantB.word),
        onSubmit: (wordA, wordB) async {
          if (!_isCurrentForm(listId, repository, sessionToken)) {
            return const PermissionException();
          }
          final result = await ref
              .read(listActionsProvider.notifier)
              .updateVariants(
                listId: listId,
                variantA: variantA,
                variantB: variantB,
                wordA: wordA,
                wordB: wordB,
              );
          return result.exceptionOrNull;
        },
      ),
    );
  }

  /// Themed AI suggestions: infer the list's theme from its pairs, propose
  /// new words, add the checked ones (user request 2026-07-11).
  Future<void> _showAiSuggestionsSheet(BuildContext context) async {
    final listId = widget.listId;
    final list = _confirmedList(ref.read(listInfoProvider(listId)));
    if (list == null) return;
    final repository = ref.read(vocabularyRepositoryProvider);
    final sessionToken = ref.read(authSessionIdentityProvider).token;
    final actions = ref.read(listActionsProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _AiSuggestionsSheet(
        listId: listId,
        langA: list.langA,
        langB: list.langB,
        canSuggest: () => _canSuggest(listId, list, repository, sessionToken),
        // The subscription offer exists only with subscriptions (V3).
        onQuota: ref.read(subscriptionsEnabledProvider)
            ? () {
                if (context.mounted &&
                    _isCurrentForm(listId, repository, sessionToken)) {
                  context.push('/paywall');
                }
              }
            : null,
        onAdd: (selected) async {
          final added = <WordPairSuggestion>[];
          for (final p in selected) {
            try {
              if (!_isCurrentForm(listId, repository, sessionToken)) {
                return (added: added, error: const PermissionException());
              }
              final result = await actions.addConcept(
                listId: listId,
                wordA: p.source,
                wordB: p.target,
                expectedPair: (list.langA, list.langB),
              );
              // A suggestion already in the list counts as added: nothing to do.
              if (result.isFailure &&
                  result.exceptionOrNull is! DuplicateException) {
                return (added: added, error: result.exceptionOrNull);
              }
              added.add(p);
            } catch (_) {
              return (added: added, error: const UnknownException());
            }
          }
          return (added: added, error: null);
        },
      ),
    );
  }
}

/// Add-word dialog with AI assistance: type one side, get translation
/// suggestions (+ voice-friendly longer forms for short words) as tappable
/// chips. The manual flow is unchanged — AI is one optional button.
class _WordPairDialog extends ConsumerStatefulWidget {
  const _WordPairDialog({
    required this.listId,
    required this.langA,
    required this.langB,
    this.canTranslate,
    this.originalWords,
    required this.onSubmit,
  });

  /// The list's language pair — drives field labels/flags and the assistant's
  /// translation direction (generic-language-pairs epic; was fr/ko-hardcoded).
  final String langA;
  final String langB;
  final String listId;
  final bool Function()? canTranslate;
  final (String, String)? originalWords;
  final Future<AppException?> Function(String wordA, String wordB) onSubmit;

  @override
  ConsumerState<_WordPairDialog> createState() => _WordPairDialogState();
}

class _WordPairDialogState extends ConsumerState<_WordPairDialog> {
  late final _wordACtrl = TextEditingController(text: widget.originalWords?.$1);
  late final _wordBCtrl = TextEditingController(text: widget.originalWords?.$2);
  final _formKey = GlobalKey<FormState>();
  bool get _editing => widget.originalWords != null;
  bool _loading = false;
  bool _saving = false;
  Result<void>? _saveResult;
  String? _saveError;
  TranslateAssist? _assist;
  String? _assistError;
  // Captured at request time so the chips fill BOTH fields consistently,
  // regardless of what the fields hold when a chip is tapped.
  String _reqWord = '';
  bool _reqFromA = true;

  @override
  void dispose() {
    _wordACtrl.dispose();
    _wordBCtrl.dispose();
    super.dispose();
  }

  Future<void> _askAssistant() async {
    final canTranslate = widget.canTranslate;
    if (_saving || _loading || canTranslate == null) return;
    final a = _wordACtrl.text.trim();
    final b = _wordBCtrl.text.trim();
    // Translate from the first filled side.
    final fromA = a.isNotEmpty || b.isEmpty;
    final word = fromA ? a : b;
    if (word.isEmpty) return;
    final route = ModalRoute.of(context);
    _reqWord = word;
    _reqFromA = fromA;
    setState(() {
      _loading = true;
      _assist = null;
      _assistError = null;
    });
    Result<TranslateAssist> result;
    try {
      final pairs = canTranslate()
          ? await ref
                .read(listActionsProvider.notifier)
                .getSuggestionContext(
                  widget.listId,
                  expectedPair: (widget.langA, widget.langB),
                )
          : null;
      if (!mounted || route?.isActive != true) return;
      result = pairs == null || !canTranslate()
          ? const Failure(PermissionException())
          : await ref
                .read(vocabAssistantProvider)
                .translate(
                  word: word,
                  sourceLang: fromA ? widget.langA : widget.langB,
                  targetLang: fromA ? widget.langB : widget.langA,
                  existingWords: [
                    for (final pair in pairs) fromA ? pair.source : pair.target,
                  ],
                );
    } catch (_) {
      result = const Failure(UnknownException());
    }
    if (!mounted || route?.isActive != true) return;
    setState(() {
      _loading = false;
      if (!canTranslate() || result.exceptionOrNull is PermissionException) {
        _assistError = 'list_detail.word_pair_changed'.tr();
        return;
      }
      result.fold(
        onSuccess: (a) => _assist = a,
        onFailure: (_) => _assistError = 'list_detail.ai_error'.tr(),
      );
    });
  }

  void _applySuggestion(String source, String target) {
    if (_saving) return;
    setState(() {
      _wordACtrl.text = _reqFromA ? source : target;
      _wordBCtrl.text = _reqFromA ? target : source;
    });
  }

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    AppException? failure;
    try {
      failure = await widget.onSubmit(
        _wordACtrl.text.trim(),
        _wordBCtrl.text.trim(),
      );
    } catch (_) {
      failure = const UnknownException();
    }
    if (!mounted) return;
    setState(
      () => _saveResult = failure == null
          ? const Success(null)
          : Failure(failure),
    );
  }

  void _consumeSaveResult() {
    final result = _saveResult;
    if (result == null) return;
    _saveResult = null;
    final failure = result.exceptionOrNull;
    if (failure == null || failure is QuotaExceededException) {
      Navigator.pop(context, failure);
      return;
    }
    _showSaveError(failure);
  }

  void _showSaveError(AppException failure) => setState(() {
    _saving = false;
    _saveError = switch (failure) {
      ValidationException() ||
      PermissionException() ||
      NotFoundException() => 'list_detail.word_pair_changed',
      DuplicateException() => 'list_detail.word_duplicate',
      StorageException() => 'common.save_failed',
      _ => 'common.error',
    };
  });

  String? _requireWord(String? input) =>
      (input?.trim().isEmpty ?? true) ? 'common.required'.tr() : null;

  @override
  Widget build(BuildContext context) {
    return WhenRouteCurrent(
      onCurrent: _saveResult == null ? null : _consumeSaveResult,
      child: _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: SizedBox(
        width: 400,
        child: ScrollAffordance(
          hint: 'v3.scroll_hint'.tr(),
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (_editing
                          ? 'list_detail.edit_dialog_title'
                          : 'list_detail.add_dialog_title')
                      .tr(),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: ValueKey(
                    _editing ? WidgetKeys.editWordFr : WidgetKeys.addWordFr,
                  ),
                  controller: _wordACtrl,
                  readOnly: _saving,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: Languages.displayName(widget.langA),
                    prefixText: '${Languages.flagFor(widget.langA)}  ',
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _requireWord,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: ValueKey(
                    _editing ? WidgetKeys.editWordKo : WidgetKeys.addWordKo,
                  ),
                  controller: _wordBCtrl,
                  readOnly: _saving,
                  decoration: InputDecoration(
                    labelText: Languages.displayName(widget.langB),
                    prefixText: '${Languages.flagFor(widget.langB)}  ',
                  ),
                  validator: _requireWord,
                ),
                if (!_editing && widget.canTranslate != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : TextButton.icon(
                            key: const ValueKey(WidgetKeys.addWordAiSuggest),
                            onPressed: _saving ? null : _askAssistant,
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                            ),
                            label: Text('list_detail.ai_translate'.tr()),
                          ),
                  ),
                  if (_assistError != null)
                    Text(
                      _assistError!,
                      style: AppTextStyles.caption.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (_assist != null) ...[
                    // Translation chips fill BOTH sides as a coherent pair
                    // (source word → translation), in list order regardless of
                    // which side was typed — tapping one never leaves a stale
                    // 'optimized' word on the other side (bug 2026-07-14).
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in _assist!.translations)
                          ActionChip(
                            avatar: const Icon(
                              Icons.translate_rounded,
                              size: 14,
                            ),
                            label: Text(
                              _reqFromA
                                  ? '$_reqWord → ${t.display}'
                                  : '${t.display} → $_reqWord',
                            ),
                            onPressed: _saving
                                ? null
                                : () => _applySuggestion(_reqWord, t.display),
                          ),
                      ],
                    ),
                    if (_assist!.voiceFriendly.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.mic_rounded,
                              size: 14,
                              color: PondPalette.action,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'list_detail.ai_voice_friendly'.tr(),
                              style: AppTextStyles.caption,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final p in _assist!.voiceFriendly)
                            ActionChip(
                              avatar: const Icon(Icons.mic_rounded, size: 14),
                              label: Text(
                                _reqFromA
                                    ? '${p.source} → ${p.target}'
                                    : '${p.target} → ${p.source}',
                              ),
                              // Voice-friendly pairs replace BOTH sides.
                              onPressed: _saving
                                  ? null
                                  : () => _applySuggestion(p.source, p.target),
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
                if (_saveError case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error.tr(),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: Text('common.cancel'.tr()),
                      ),
                      FilledButton(
                        key: ValueKey(
                          _editing
                              ? WidgetKeys.editWordConfirm
                              : WidgetKeys.addWordConfirm,
                        ),
                        onPressed: _saving ? null : _submit,
                        child: Text(
                          (_editing
                                  ? 'list_detail.edit_confirm'
                                  : 'list_detail.add_confirm')
                              .tr(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

typedef _SuggestionAddResult = ({
  List<WordPairSuggestion> added,
  AppException? error,
});

class _AiSuggestionsSheet extends ConsumerStatefulWidget {
  const _AiSuggestionsSheet({
    required this.listId,
    required this.langA,
    required this.langB,
    required this.canSuggest,
    required this.onAdd,
    this.onQuota,
  });
  final String listId;
  final String langA, langB;
  final bool Function() canSuggest;
  final Future<_SuggestionAddResult> Function(List<WordPairSuggestion> selected)
  onAdd;
  final VoidCallback? onQuota;

  @override
  ConsumerState<_AiSuggestionsSheet> createState() =>
      _AiSuggestionsSheetState();
}

class _AiSuggestionsSheetState extends ConsumerState<_AiSuggestionsSheet> {
  ThemedSuggestions? _result;
  String? _error;
  final _selected = <int>{};
  final _added = <int>{};
  AppException? _addError;
  _SuggestionAddResult? _addResult;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetch();
    });
  }

  Future<void> _fetch() async {
    final route = ModalRoute.of(context);
    Result<ThemedSuggestions> result;
    try {
      final pairs = widget.canSuggest()
          ? await ref
                .read(listActionsProvider.notifier)
                .getSuggestionContext(
                  widget.listId,
                  expectedPair: (widget.langA, widget.langB),
                )
          : null;
      if (!mounted || route?.isActive != true) return;
      result = pairs == null || !widget.canSuggest()
          ? const Failure(PermissionException())
          : await ref
                .read(vocabAssistantProvider)
                .suggest(
                  sourceLang: widget.langA,
                  targetLang: widget.langB,
                  existingPairs: pairs,
                );
    } catch (_) {
      result = const Failure(UnknownException());
    }
    if (!mounted || route?.isActive != true) return;
    setState(() {
      if (!widget.canSuggest() ||
          result.exceptionOrNull is PermissionException) {
        _error = 'list_detail.word_pair_changed'.tr();
        return;
      }
      result.fold(
        onSuccess: (r) {
          _result = r;
          _selected.addAll(List.generate(r.pairs.length, (i) => i));
        },
        onFailure: (_) => _error = 'list_detail.ai_error'.tr(),
      );
    });
  }

  Future<void> _addSelected() async {
    if (_adding || _selected.isEmpty) return;
    setState(() => _adding = true);
    final result = await widget.onAdd([
      for (final i in _selected) _result!.pairs[i],
    ]);
    if (!mounted) return;
    setState(() => _addResult = result);
  }

  void _consumeAddResult() {
    final result = _addResult;
    if (result == null) return;
    _addResult = null;
    setState(() {
      _adding = false;
      _addError = result.error;
      final completed = _selected
          .where((i) => result.added.contains(_result!.pairs[i]))
          .toList();
      _added.addAll(completed);
      _selected.removeAll(completed);
    });
    if (result.error == null && _selected.isEmpty) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return WhenRouteCurrent(
      onCurrent: _addResult == null ? null : _consumeAddResult,
      child: _buildSheet(),
    );
  }

  Widget _buildSheet() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  style: AppTextStyles.caption.copyWith(color: AppColors.rose),
                ),
              )
            : _result == null
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'list_detail.ai_suggest_title'.tr(
                      namedArgs: {'theme': _result!.theme},
                    ),
                    style: AppTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _result!.pairs.length,
                      itemBuilder: (ctx, i) {
                        final p = _result!.pairs[i];
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _selected.contains(i) || _added.contains(i),
                          subtitle: _added.contains(i)
                              ? Text('list_detail.ai_added'.tr())
                              : null,
                          onChanged: _adding || _added.contains(i)
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    _selected.add(i);
                                  } else {
                                    _selected.remove(i);
                                  }
                                }),
                          title: Text('${p.source}  —  ${p.target}'),
                        );
                      },
                    ),
                  ),
                  if (_addError != null) ...[
                    Text(
                      'list_detail.ai_add_partial'.tr(
                        namedArgs: {
                          'added': '${_added.length}',
                          'remaining': '${_selected.length}',
                        },
                      ),
                      style: AppTextStyles.caption,
                    ),
                    Text(
                      (_addError is QuotaExceededException
                              ? 'list_detail.ai_add_quota'
                              : 'list_detail.ai_add_error')
                          .tr(),
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.rose,
                      ),
                    ),
                    if (_addError is QuotaExceededException &&
                        widget.onQuota != null)
                      TextButton(
                        onPressed: _adding ? null : widget.onQuota,
                        child: Text('profile.upgrade_button'.tr()),
                      ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey(WidgetKeys.listDetailAiAddSelected),
                      onPressed: _selected.isEmpty || _adding
                          ? null
                          : _addSelected,
                      child: Text(
                        _adding
                            ? '…'
                            : 'list_detail.ai_add_selected'.tr(
                                namedArgs: {'n': '${_selected.length}'},
                              ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ── Word row ──────────────────────────────────────────────────────────────────

class _WordTile extends ConsumerWidget {
  const _WordTile({
    super.key,
    required this.word,
    required this.list,
    required this.known,
    required this.first,
    required this.onEdit,
    required this.handle,
  });

  final ListWord word;
  final VocabularyList list;

  /// Null: it could not be read.
  final bool? known;
  final bool first;

  /// Null outside the edit mode, as [handle], which moves the word [name].
  final void Function(WordVariant, WordVariant)? onEdit;
  final Widget Function(String name)? handle;

  WordVariant? _variant(String lang) => word.variants
      .where((variant) => variant.langCode == lang && !variant.isDeleted)
      .firstOrNull;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = _variant(list.langA);
    final target = _variant(list.langB);
    final baseWord = base?.word ?? '—';
    final targetWord = target?.word ?? '—';
    final name = base == null ? targetWord : baseWord;
    final onEdit = this.onEdit;
    final edit = onEdit != null && base != null && target != null
        ? () => onEdit(base, target)
        : null;
    final style = IconButton.styleFrom(
      minimumSize: const Size.square(48),
      visualDensity: VisualDensity.standard,
      foregroundColor: PondPalette.link,
    );
    final row = PondWordRow(
      target: targetWord,
      base: baseWord,
      known: known ?? false,
      showState: known != null,
      actionsWidth: edit == null ? 96 : 144,
      actions: handle == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edit != null)
                  IconButton(
                    key: ValueKey(WidgetKeys.conceptEditIcon(baseWord)),
                    tooltip: 'list_detail.edit_word_action'.tr(
                      namedArgs: {'word': baseWord},
                    ),
                    style: style,
                    onPressed: edit,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                IconButton(
                  key: ValueKey(WidgetKeys.conceptDeleteIcon(baseWord)),
                  tooltip: 'list_detail.delete_word_action'.tr(
                    namedArgs: {'word': name},
                  ),
                  style: style,
                  onPressed: () => _delete(context, ref, baseWord, targetWord),
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
                handle!(name),
              ],
            ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!first)
              Divider(height: 1, color: PondPalette.ink.withValues(alpha: .12)),
            edit == null
                ? row
                : GestureDetector(
                    onTap: edit,
                    excludeFromSemantics: true,
                    child: row,
                  ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    String wordA,
    String wordB,
  ) async {
    final isCurrent = captureListSession(context, ref);
    final actions = ref.read(listActionsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showPondDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('list_detail.delete_dialog_title'.tr()),
        content: Text(
          'list_detail.delete_dialog_body'.tr(
            namedArgs: {'wordA': wordA, 'wordB': wordB},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            key: const ValueKey(WidgetKeys.deleteWordConfirm),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('common.delete'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true || !isCurrent()) return;
    final result = await actions.deleteConcept(word.concept.id);
    if (result.isFailure) {
      messenger.showSnackBar(
        SnackBar(content: Text('common.delete_failed'.tr())),
      );
    }
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAddTap});
  final VoidCallback onAddTap;

  @override
  Widget build(BuildContext context) => PondCard(
    tilted: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'list_detail.empty_title'.tr(),
          style: PondText.title.copyWith(color: PondPalette.ink),
        ),
        const SizedBox(height: 8),
        Text(
          'list_detail.empty_subtitle'.tr(),
          style: PondText.body.copyWith(color: PondPalette.inkSecondary),
        ),
        const SizedBox(height: 16),
        PondMainButton(
          key: const ValueKey(WidgetKeys.listDetailAddWord),
          label: 'list_detail.empty_button'.tr(),
          onPressed: onAddTap,
        ),
      ],
    ),
  );
}
