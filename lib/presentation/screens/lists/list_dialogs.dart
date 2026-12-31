import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/failure.dart';
import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../navigation/shell_route_visibility.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/purchases/purchase_provider.dart'
    show subscriptionsEnabledProvider;
import '../../providers/settings/create_list_pair_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';

/// Whether the learner and the data are still those of now, asked later.
bool Function() captureListSession(BuildContext context, WidgetRef ref) {
  final repository = ref.read(vocabularyRepositoryProvider);
  final identity = ref.read(authSessionIdentityProvider);
  final token = identity.token;
  return () =>
      context.mounted &&
      identical(token, identity.token) &&
      identical(repository, ref.read(vocabularyRepositoryProvider));
}

/// Asks for the name and the languages of a new list, then creates it.
Future<void> showCreateListDialog(BuildContext context, WidgetRef ref) async {
  final isCurrent = captureListSession(context, ref);
  final actions = ref.read(listActionsProvider.notifier);
  final (String, String) defaultPair =
      ref.read(createListPairProvider) ??
      ref.read<(String, String)>(defaultPairProvider);
  final quotaExceeded = await showPondDialog<bool>(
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

/// Asks for the new name of a list, then gives it.
Future<void> showRenameListDialog(
  BuildContext context,
  WidgetRef ref,
  VocabularyList list,
) {
  final isCurrent = captureListSession(context, ref);
  final actions = ref.read(listActionsProvider.notifier);
  return showPondDialog<void>(
    context: context,
    builder: (_) => _ListNameDialog(
      title: 'lists.rename_dialog_title'.tr(),
      initialName: list.name,
      confirmLabel: 'lists.rename_dialog_confirm'.tr(),
      isCurrent: isCurrent,
      onConfirm: (name) => actions.renameList(list.id, name),
    ),
  );
}

/// Asks before a list goes with its words. True: the learner agreed.
Future<bool> confirmDeleteList(BuildContext context, String name) async =>
    await showPondDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('lists.delete_dialog_title'.tr()),
        content: Text('lists.delete_dialog_body'.tr(namedArgs: {'name': name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            key: const ValueKey(WidgetKeys.listDeleteConfirm),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('lists.delete_confirm'.tr()),
          ),
        ],
      ),
    ) ??
    false;

class _ListNameDialog extends StatefulWidget {
  const _ListNameDialog({
    required this.title,
    required this.initialName,
    required this.isCurrent,
    required this.onConfirm,
    required this.confirmLabel,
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
  bool _failed = false;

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
    setState(() {
      _saving = true;
      _failed = false;
    });
    final result = await widget.onConfirm(name);
    if (!mounted) return;
    setState(() {
      _done = result.isSuccess;
      _failed = result.isFailure;
      _saving = result.isSuccess;
    });
  }

  @override
  Widget build(BuildContext context) {
    return WhenRouteCurrent(
      onCurrent: _done ? () => Navigator.pop(context) : null,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: TextField(
          key: const ValueKey(WidgetKeys.listNameField),
          controller: _name,
          readOnly: _saving,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'lists.name_field_label'.tr(),
            errorText: _failed ? 'common.save_failed'.tr() : null,
          ),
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('lists.create_error_fallback'.tr())));
  }

  Widget _langColumn(
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
        ),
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
    final source = _langColumn(
      'lists.create_lang_source'.tr(),
      _langA,
      (v) => setState(() => _langA = v),
    );
    final target = _langColumn(
      'lists.create_lang_target'.tr(),
      _langB,
      (v) => setState(() => _langB = v),
    );
    final stacked = isTooNarrow(
      context,
      MediaQuery.sizeOf(context).width,
      needed: 300,
    );
    return WhenRouteCurrent(
      onCurrent: _result == null ? null : _consumeResult,
      child: AlertDialog(
        scrollable: true,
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
            if (stacked) ...[
              source,
              const SizedBox(height: 16),
              target,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: source),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Icon(Icons.arrow_forward, size: 18),
                  ),
                  Expanded(child: target),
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
