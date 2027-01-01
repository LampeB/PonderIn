import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/languages.dart';
import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';
import '../../domain/entities/vocabulary_list.dart';
import '../../domain/entities/word_variant.dart';
import '../providers/lists/vocabulary_provider.dart';
import 'hangul_text.dart';
import 'pond_dialog.dart';
import 'scroll_affordance.dart';

Future<void> showListPreviewSheet(BuildContext context, VocabularyList list) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Theme(
        data: pondPaperTheme(context),
        child: _ListPreviewSheet(list: list),
      ),
    );

// ── List preview sheet ────────────────────────────────────────────────────────

/// Read-only peek at a list's word pairs, opened from the peek icon on a list
/// tile so the user can see "what's in it" before choosing it.
class _ListPreviewSheet extends ConsumerWidget {
  const _ListPreviewSheet({required this.list});
  final VocabularyList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wordsAsync = ref.watch(listWordsProvider(list.id));
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .7,
        ),
        child: ScrollAffordance.slivers(
          hint: 'v3.scroll_hint'.tr(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: HangulText(list.name, style: PondText.title),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${Languages.flagFor(list.langA)} → ${Languages.flagFor(list.langB)}',
                      style: PondText.body.copyWith(color: PondPalette.ink),
                    ),
                  ],
                ),
              ),
            ),
            wordsAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(
                      color: PondPalette.action,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ),
              error: (_, _) => SliverToBoxAdapter(
                child: Text(
                  'common.error'.tr(),
                  style: PondText.body.copyWith(color: PondPalette.ink),
                ),
              ),
              data: (words) {
                if (words.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'list_detail.empty_subtitle'.tr(),
                        style: PondText.body.copyWith(color: PondPalette.ink),
                      ),
                    ),
                  );
                }
                return SliverList.separated(
                  itemCount: words.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: PondPalette.inkSecondary.withValues(alpha: .3),
                  ),
                  itemBuilder: (_, i) => _PreviewRow(
                    words: words[i].variants,
                    langA: list.langA,
                    langB: list.langB,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.words,
    required this.langA,
    required this.langB,
  });
  final List<WordVariant> words;
  final String langA;
  final String langB;

  @override
  Widget build(BuildContext context) {
    String wordFor(String lang) {
      for (final v in words) {
        if (v.langCode == lang && !v.isDeleted) return v.word;
      }
      return '—';
    }

    TextStyle styleFor(String lang, Color color) =>
        (Languages.usesHangul(lang) ? PondText.koreanTitle : PondText.button)
            .copyWith(color: color);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              wordFor(langA),
              style: styleFor(langA, PondPalette.ink),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              wordFor(langB),
              textAlign: TextAlign.end,
              style: styleFor(langB, PondPalette.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
