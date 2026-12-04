import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/script_course.dart';
import '../../providers/script/script_provider.dart';
import '../../widgets/dotted_ground.dart';
import '../../widgets/frosted_box.dart';

/// Niveau 0 (design/map/niveau-0.md): the letter clusters of a writing
/// course, each with its letters and romanisation, a practice and the best
/// score. Optional and never blocking; clusters can be done in any order.
class ScriptCourseScreen extends ConsumerWidget {
  const ScriptCourseScreen({super.key, required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final course = ref.watch(scriptCourseProvider(lang));
    final best =
        ref.watch(scriptBestScoresProvider(lang)).valueOrNull ??
        const <String, int>{};
    return Scaffold(
      key: const ValueKey(WidgetKeys.screenScriptCourse),
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'common.back'.tr(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/grammar'),
        ),
        title: Text('script.title'.tr()),
      ),
      body: Stack(
        children: [
          const DottedGround(),
          course.when(
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: AppColors.clay,
                strokeWidth: 2,
              ),
            ),
            error: (_, _) => Center(child: Text('common.error'.tr())),
            data: (course) => course == null
                ? Center(child: Text('common.error'.tr()))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      Text(
                        'script.intro'.tr(),
                        style: AppTextStyles.body.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final cluster in course.clusters) ...[
                        _ClusterCard(
                          lang: lang,
                          cluster: cluster,
                          best: best[cluster.id],
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ClusterCard extends StatelessWidget {
  const _ClusterCard({
    required this.lang,
    required this.cluster,
    required this.best,
  });

  final String lang;
  final ScriptCluster cluster;
  final int? best;

  @override
  Widget build(BuildContext context) {
    final locale = uiLocaleCode(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final read = (best ?? 0) >= scriptPassScore;
    return FrostedBox(
      key: ValueKey(WidgetKeys.scriptCluster(cluster.id)),
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                read ? Icons.verified_rounded : Icons.translate_rounded,
                size: 18,
                color: read ? AppColors.teal : AppColors.clay,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cluster.title(locale),
                  style: AppTextStyles.fig(16, FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            cluster.intro(locale),
            style: AppTextStyles.body.copyWith(color: muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final letter in cluster.letters)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.outline.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        letter.glyph,
                        style: AppTextStyles.kr(22, FontWeight.w600),
                      ),
                      Text(
                        letter.romanization,
                        style: AppTextStyles.caption.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (best != null)
            Text(
              'script.best'.tr(namedArgs: {'score': '$best'}),
              style: AppTextStyles.caption.copyWith(color: muted),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: ValueKey(WidgetKeys.scriptPractice(cluster.id)),
              onPressed: () => context.push('/script/$lang/${cluster.id}'),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text('script.practice'.tr()),
            ),
          ),
        ],
      ),
    );
  }
}
