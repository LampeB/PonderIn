import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';
import '../../navigation/shell_route_visibility.dart';
import '../../navigation/share_origin.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/purchases/purchase_provider.dart'
    show subscriptionsEnabledProvider;
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../providers/settings/create_list_pair_provider.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/failure.dart';
import '../../../core/languages.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../widgets/dotted_ground.dart';
import '../../widgets/frosted_box.dart';

// Freeze the loading shimmer under test — it animates forever and would keep the
// widget tree from ever settling.
const _kTestMode = bool.fromEnvironment('TEST_MODE');

class ListsScreen extends ConsumerWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listsAsync = ref.watch(myListsProvider);
    // A share link needs the account server: V1 has none, so the list menu
    // offers no link (V1-06).
    final accounts = ref.watch(accountsEnabledProvider);

    return Scaffold(
      key: const ValueKey(WidgetKeys.screenLists),
      // Background from AppTheme.scaffoldBackgroundColor.
      appBar: AppBar(
        // AppBarTheme provides title style and icon colors.
        title: Text('lists.title'.tr()),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    const Icon(Icons.file_download_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text('lists.menu_import'.tr()),
                  ],
                ),
              ),
            ],
            onSelected: (v) async {
              if (v == 'import') await _importList(context, ref);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          const DottedGround(),
          listsAsync.when(
            loading: () => const _ListsShimmer(),
            error: (e, _) => Center(
              child: Text(
                'lists.error_loading'.tr(),
                style: AppTextStyles.caption.copyWith(color: AppColors.rose),
              ),
            ),
            data: (lists) => lists.isEmpty
                ? _EmptyState(
                    onCreateTap: () => _showCreateDialog(context, ref),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    itemCount: lists.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _ListCard(
                      key: ValueKey(lists[i].id),
                      list: lists[i],
                      accentColor: AppColors
                          .listPalette[i % AppColors.listPalette.length],
                      onTap: () => context.push('/lists/${lists[i].id}'),
                      onRename: () => _showRenameDialog(
                        ctx,
                        ref,
                        lists[i].id,
                        lists[i].name,
                      ),
                      onExport: (trigger) =>
                          _exportList(trigger, ref, lists[i].id, lists[i].name),
                      onShare: accounts
                          ? (trigger) => _generateAndShareLink(
                              trigger,
                              ref,
                              lists[i].id,
                              lists[i].name,
                            )
                          : null,
                      onDelete: () =>
                          _confirmDelete(ctx, ref, lists[i].id, lists[i].name),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey(WidgetKeys.listsFab),
        onPressed: () => _showCreateDialog(context, ref),
        backgroundColor: AppColors.clay,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        icon: const Icon(Icons.add, size: 20),
        label: Text(
          'lists.fab_new'.tr(),
          style: AppTextStyles.fig(14, FontWeight.w700),
        ),
      ),
    );
  }

  // ── Actions ──────────────────────────────────────────────────────────────────

  bool Function() _captureListSession(BuildContext context, WidgetRef ref) {
    final repository = ref.read(vocabularyRepositoryProvider);
    final identity = ref.read(authSessionIdentityProvider);
    final token = identity.token;
    return () =>
        context.mounted &&
        identical(token, identity.token) &&
        identical(repository, ref.read(vocabularyRepositoryProvider));
  }

  Future<void> _importList(BuildContext context, WidgetRef ref) async {
    final isCurrent = _captureListSession(context, ref);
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

  Future<void> _exportList(
    BuildContext context,
    WidgetRef ref,
    String listId,
    String listName,
  ) async {
    final isCurrent = _captureListSession(context, ref);
    final origin = captureShareOrigin(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref
        .read(listActionsProvider.notifier)
        .exportList(listId, listName, shareOrigin: origin);
    if (error != null && isCurrent() && origin() != null) {
      messenger.showSnackBar(SnackBar(content: Text('common.error'.tr())));
    }
  }

  Future<void> _generateAndShareLink(
    BuildContext context,
    WidgetRef ref,
    String listId,
    String listName,
  ) async {
    final isCurrent = _captureListSession(context, ref);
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
                ? result.exceptionOrNull!.message
                : 'lists.share_link_error_fallback'.tr(),
          ),
        ),
      );
    }
  }

  Future<void> _showCreateDialog(BuildContext context, WidgetRef ref) async {
    final isCurrent = _captureListSession(context, ref);
    final actions = ref.read(listActionsProvider.notifier);
    final (String, String) defaultPair =
        ref.read(createListPairProvider) ??
        ref.read<(String, String)>(defaultPairProvider);
    final quotaExceeded = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateListDialog(
        isCurrent: isCurrent,
        initialLangA: defaultPair.$1,
        initialLangB: defaultPair.$2,
        onConfirm: (name, langA, langB) =>
            actions.createList(name, null, langA: langA, langB: langB),
        onSuccess: (langA, langB) => unawaited(
          ref.read(createListPairProvider.notifier).set(langA, langB),
        ),
      ),
    );

    // Only with subscriptions (V3): V1 and V2 have no cap and no
    // subscription offer (V1-06, V1-05).
    if (quotaExceeded == true &&
        context.mounted &&
        isCurrent() &&
        ref.read(subscriptionsEnabledProvider)) {
      context.push('/paywall');
    }
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    String listId,
    String current,
  ) async {
    final isCurrent = _captureListSession(context, ref);
    final actions = ref.read(listActionsProvider.notifier);
    await showDialog<void>(
      context: context,
      builder: (_) => _ListNameDialog(
        title: 'lists.rename_dialog_title'.tr(),
        initialName: current,
        confirmLabel: 'lists.rename_dialog_confirm'.tr(),
        isCurrent: isCurrent,
        onConfirm: (name) => actions.renameList(listId, name),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String listId,
    String name,
  ) async {
    final isCurrent = _captureListSession(context, ref);
    final actions = ref.read(listActionsProvider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        // dialogTheme provides title/content colors automatically.
        title: Text('lists.delete_dialog_title'.tr()),
        content: Text('lists.delete_dialog_body'.tr(namedArgs: {'name': name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.rose),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'lists.delete_confirm'.tr(),
              style: AppTextStyles.fig(
                14,
                FontWeight.w600,
              ).copyWith(color: AppColors.rose),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && isCurrent()) {
      await actions.deleteList(listId);
    }
  }
}

// ── List card ─────────────────────────────────────────────────────────────────

class _ListCard extends StatelessWidget {
  const _ListCard({
    super.key,
    required this.list,
    required this.accentColor,
    required this.onTap,
    required this.onRename,
    required this.onExport,
    this.onShare,
    required this.onDelete,
  });

  final VocabularyList list;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final ValueChanged<BuildContext> onExport;
  final ValueChanged<BuildContext>? onShare;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    final faint = isDark ? AppColors.onDarkFaint : AppColors.faint;

    return GestureDetector(
      onTap: onTap,
      child: FrostedBox(
        borderRadius: BorderRadius.circular(20),
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            // Palette accent dot
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 14),
            // Name + count
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    list.name,
                    style: AppTextStyles.fig(
                      15,
                      FontWeight.w600,
                    ).copyWith(color: cs.onSurface),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    // Count first: it stays readable if the line is cut.
                    '${list.wordCount} ${list.wordCount == 1 ? 'lists.list_word_count_one'.tr() : 'lists.list_word_count_other'.tr()}'
                    ' · ${list.langA.toUpperCase()} → ${list.langB.toUpperCase()}',
                    style: AppTextStyles.caption.copyWith(color: muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            // Kebab menu
            Builder(
              builder: (trigger) => PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: faint, size: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                itemBuilder: (ctx) => [
                  _menuItem(
                    ctx,
                    'rename',
                    Icons.edit_outlined,
                    'lists.menu_rename'.tr(),
                  ),
                  _menuItem(
                    ctx,
                    'export',
                    Icons.ios_share_outlined,
                    'lists.menu_export'.tr(),
                  ),
                  if (onShare != null)
                    _menuItem(
                      ctx,
                      'share',
                      Icons.link_outlined,
                      'lists.menu_share_link'.tr(),
                    ),
                  _menuItem(
                    ctx,
                    'delete',
                    Icons.delete_outline,
                    'lists.menu_delete'.tr(),
                    isDestructive: true,
                  ),
                ],
                onSelected: (v) {
                  if (v == 'rename') onRename();
                  if (v == 'export') onExport(trigger);
                  if (v == 'share') onShare?.call(trigger);
                  if (v == 'delete') onDelete();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    BuildContext context,
    String value,
    IconData icon,
    String label, {
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? AppColors.rose
        : Theme.of(context).colorScheme.onSurface;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: AppTextStyles.fig(
              14,
              FontWeight.w500,
            ).copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

// ── Shimmer placeholder ────────────────────────────────────────────────────────

class _ListsShimmer extends StatelessWidget {
  const _ListsShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      enabled: !_kTestMode,
      baseColor: const Color(0xFFE8E0D4),
      highlightColor: const Color(0xFFF4EFE8),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        itemCount: 5,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, _) => Container(
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreateTap});
  final VoidCallback onCreateTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    final faint = isDark ? AppColors.onDarkFaint : AppColors.faint;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmark_border, size: 56, color: faint),
            const SizedBox(height: 16),
            Text(
              'lists.empty_title'.tr(),
              style: AppTextStyles.grotesk(
                20,
                FontWeight.w700,
              ).copyWith(color: cs.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              'lists.empty_subtitle'.tr(),
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: muted),
            ),
            const SizedBox(height: 28),
            GestureDetector(
              onTap: onCreateTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppColors.clay,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'lists.empty_button'.tr(),
                  style: AppTextStyles.fig(
                    15,
                    FontWeight.w700,
                  ).copyWith(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── List name dialog ──────────────────────────────────────────────────────────

class _ListNameDialog extends StatefulWidget {
  const _ListNameDialog({
    required this.title,
    required this.initialName,
    required this.isCurrent,
    required this.onConfirm,
    this.confirmLabel = '',
  });
  final String title;
  final String initialName;
  final String confirmLabel;
  final bool Function() isCurrent;
  final Future<Result<VocabularyList>> Function(String) onConfirm;

  @override
  State<_ListNameDialog> createState() => _ListNameDialogState();
}

class _ListNameDialogState extends State<_ListNameDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  bool _saving = false;
  bool _done = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (_saving || name.isEmpty || name == widget.initialName) return;
    if (!widget.isCurrent()) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    await widget.onConfirm(name);
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    return WhenRouteCurrent(
      onCurrent: _done ? () => Navigator.pop(context) : null,
      child: AlertDialog(
        title: Text(widget.title),
        content: TextField(
          key: const ValueKey(WidgetKeys.listNameField),
          controller: _name,
          readOnly: _saving,
          autofocus: true,
          decoration: InputDecoration(labelText: 'lists.name_field_label'.tr()),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            key: const ValueKey(WidgetKeys.listNameConfirm),
            onPressed: _saving ? null : _submit,
            child: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}

/// Create-list dialog with a language-pair picker: a name plus "I speak"
/// (langA) → "I'm learning" (langB). The chosen pair is stored on the list and
/// drives quiz directions, voices and fonts (generic-language-pairs epic).
class _CreateListDialog extends StatefulWidget {
  const _CreateListDialog({
    required this.isCurrent,
    required this.onConfirm,
    required this.onSuccess,
    required this.initialLangA,
    required this.initialLangB,
  });
  final bool Function() isCurrent;
  final Future<Result<VocabularyList>> Function(String name, String a, String b)
  onConfirm;
  final void Function(String a, String b) onSuccess;

  /// Last free-list pair, falling back to the active header pair.
  final String initialLangA;
  final String initialLangB;

  @override
  State<_CreateListDialog> createState() => _CreateListDialogState();
}

class _CreateListDialogState extends State<_CreateListDialog> {
  final _name = TextEditingController();
  late String _langA = widget.initialLangA;
  late String _langB = widget.initialLangB;
  bool _saving = false;
  Result<VocabularyList>? _result;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (_saving || name.isEmpty) return;
    if (!widget.isCurrent()) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    final result = await widget.onConfirm(name, _langA, _langB);
    if (mounted) setState(() => _result = result);
  }

  void _consumeResult() {
    final result = _result;
    if (result == null) return;
    if (!widget.isCurrent()) {
      Navigator.pop(context);
      return;
    }
    if (result.isSuccess) {
      widget.onSuccess(_langA, _langB);
      Navigator.pop(context);
      return;
    }
    if (result.exceptionOrNull is QuotaExceededException) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _result = null;
      _saving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.exceptionOrNull?.message ?? 'lists.create_error_fallback'.tr(),
        ),
      ),
    );
  }

  Widget _langColumn(
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.eyebrowSm),
        DropdownButton<String>(
          value: value,
          isExpanded: true,
          onChanged: _saving
              ? null
              : (v) {
                  if (v != null) onChanged(v);
                },
          items: [
            for (final code in Languages.supported)
              DropdownMenuItem(
                value: code,
                child: Text(Languages.autonym(code)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return WhenRouteCurrent(
      onCurrent: _result == null ? null : _consumeResult,
      child: AlertDialog(
        title: Text('lists.create_dialog_title'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey(WidgetKeys.listNameField),
              controller: _name,
              readOnly: _saving,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'lists.name_field_label'.tr(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _langColumn(
                    'lists.create_lang_source'.tr(),
                    _langA,
                    (v) => setState(() => _langA = v),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(Icons.arrow_forward, size: 18),
                ),
                Expanded(
                  child: _langColumn(
                    'lists.create_lang_target'.tr(),
                    _langB,
                    (v) => setState(() => _langB = v),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            key: const ValueKey(WidgetKeys.listNameConfirm),
            onPressed: _saving ? null : _submit,
            child: Text('lists.create_dialog_confirm'.tr()),
          ),
        ],
      ),
    );
  }
}
