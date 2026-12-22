import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/number_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/quiz_session.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/quiz/streak_provider.dart';
import '../../widgets/dotted_ground.dart';
import '../../widgets/frosted_box.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(quizHistoryProvider);
    final masteredAsync = ref.watch(masteredOverTimeProvider);
    final totalsAsync = ref.watch(statsTotalsProvider);
    final masteredWords = ref.watch(masteredWordsProvider).valueOrNull;
    final streak = ref.watch(displayedStreakProvider);

    return Scaffold(
      key: const ValueKey(WidgetKeys.screenStats),
      appBar: AppBar(
        // As a root tab there is nothing to go back to (V1-12): Back only
        // when Progress was pushed, for example from the profile.
        automaticallyImplyLeading: false,
        leading: context.canPop()
            ? IconButton(
                tooltip: 'common.back'.tr(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => context.pop(),
              )
            : null,
        title: Text('stats.title'.tr()),
      ),
      body: Stack(
        children: [
          const DottedGround(),
          historyAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: AppColors.clay,
                strokeWidth: 2,
              ),
            ),
            error: (_, _) => Center(child: Text('common.error'.tr())),
            data: (sessions) {
              // If the totals cannot be read, fall back to the listed
              // history rather than a dash that never resolves.
              final totals =
                  totalsAsync.asData?.value ??
                  (totalsAsync.hasError
                      ? (
                          sessions: sessions.length,
                          cards: sessions.fold<int>(
                            0,
                            (sum, s) => sum + s.cardCount,
                          ),
                        )
                      : null);

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  // ── Summary row ──────────────────────────────────────────
                  Row(
                    children: [
                      _StatChip(
                        label: 'stats.chip_sessions'.tr(),
                        value: totals == null
                            ? '—'
                            : formatCount(context, totals.sessions),
                        color: AppColors.clayText,
                        darkColor: AppColors.clayDark,
                      ),
                      const SizedBox(width: 10),
                      _StatChip(
                        label: 'stats.chip_cards'.tr(),
                        value: totals == null
                            ? '—'
                            : formatCount(context, totals.cards),
                        color: AppColors.tealButton,
                        darkColor: AppColors.tealDark,
                      ),
                      const SizedBox(width: 10),
                      _StatChip(
                        label: 'stats.chip_mastered'.tr(),
                        // No fallback: the last session's count may be wrong.
                        value: masteredWords == null
                            ? '—'
                            : formatCount(context, masteredWords),
                        color: const Color(0xFF7C5CBF),
                        darkColor: const Color(0xFFA58BE0),
                      ),
                      const SizedBox(width: 10),
                      _StatChip(
                        label: 'stats.chip_streak'.tr(),
                        value: 'stats.streak_value'.tr(
                          namedArgs: {'count': formatCount(context, streak)},
                        ),
                        color: AppColors.roseText,
                        darkColor: AppColors.roseDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // ── Mastered words chart ──────────────────────────────────
                  _SectionLabel('stats.section_mastered_chart'.tr()),
                  const SizedBox(height: 12),
                  masteredAsync.when(
                    loading: () => const SizedBox(
                      height: 160,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.clay,
                          strokeWidth: 2,
                        ),
                      ),
                    ),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (points) => _MasteredChart(points: points),
                  ),
                  const SizedBox(height: 28),

                  // ── Recent sessions ───────────────────────────────────────
                  if (sessions.isNotEmpty) ...[
                    _SectionLabel('stats.section_recent_sessions'.tr()),
                    const SizedBox(height: 12),
                    ...sessions.take(30).map((s) => _SessionTile(session: s)),
                  ] else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Text(
                          'stats.sessions_empty'.tr(),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.body.copyWith(
                            color: _muted(context),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ── Summary chip ──────────────────────────────────────────────────────────────

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
    required this.darkColor,
  });
  final String label;
  final String value;

  /// Figure colour on the light ground, and on the dark one: each reads at
  /// 4.5:1 or more on its card (V1-11).
  final Color color;
  final Color darkColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: FrostedBox(
        borderRadius: BorderRadius.circular(14),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              style: AppTextStyles.grotesk(20, FontWeight.w800).copyWith(
                color: Theme.of(context).brightness == Brightness.dark
                    ? darkColor
                    : color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: AppTextStyles.eyebrowSm.copyWith(color: _muted(context)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.eyebrowSm.copyWith(color: _muted(context)),
    );
  }
}

// ── Mastered-over-time chart ──────────────────────────────────────────────────

class _MasteredChart extends StatelessWidget {
  const _MasteredChart({required this.points});
  final List<(DateTime, int)> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return FrostedBox(
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            'stats.chart_empty'.tr(),
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: _muted(context)),
          ),
        ),
      );
    }

    // Build FlSpots — x = session index, y = mastered count.
    final spots = points.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.$2.toDouble());
    }).toList();

    final maxY = points.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = const Color(0xFF7C5CBF);
    final gridColor = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.07,
    );

    return FrostedBox(
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(12, 20, 20, 12),
      child: SizedBox(
        height: 180,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: (spots.length - 1).toDouble().clamp(1, double.infinity),
            minY: 0,
            maxY: (maxY * 1.2).clamp(1, double.infinity),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: ((maxY / 4).clamp(
                1,
                double.infinity,
              )).roundToDouble(),
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: gridColor, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 32,
                  interval: ((maxY / 4).clamp(
                    1,
                    double.infinity,
                  )).roundToDouble(),
                  getTitlesWidget: (v, _) => Text(
                    formatCount(context, v.toInt()),
                    style: AppTextStyles.eyebrowSm.copyWith(
                      color: _muted(context),
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: (spots.length / 4).clamp(1, double.infinity),
                  getTitlesWidget: (v, _) {
                    final idx = v.toInt();
                    if (idx < 0 || idx >= points.length) {
                      return const SizedBox.shrink();
                    }
                    final d = points[idx].$1;
                    return Text(
                      // The language's numeric order ("7/14" in English,
                      // "14/7" in French).
                      'date.day_month_numeric'.tr(
                        namedArgs: {'day': '${d.day}', 'month': '${d.month}'},
                      ),
                      style: AppTextStyles.eyebrowSm.copyWith(
                        color: _muted(context),
                        fontSize: 10,
                      ),
                    );
                  },
                ),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                curveSmoothness: 0.35,
                color: lineColor,
                barWidth: 2.5,
                dotData: FlDotData(
                  show: spots.length <= 12,
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 3,
                    color: lineColor,
                    strokeColor: Colors.transparent,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      lineColor.withValues(alpha: 0.18),
                      lineColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Session tile ──────────────────────────────────────────────────────────────

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});
  final QuizSession session;

  IconData _modeIcon(QuizMode m) => switch (m) {
    QuizMode.voice => Icons.mic_rounded,
    QuizMode.handsFree => Icons.headphones_rounded,
    QuizMode.flashcard => Icons.style_rounded,
    QuizMode.typing => Icons.keyboard_rounded,
  };

  String _dirLabel(QuizDirectionChoice d) => switch (d) {
    QuizDirectionChoice.frToKo => 'stats.session_dir_fr_to_kr'.tr(),
    QuizDirectionChoice.koToFr => 'stats.session_dir_kr_to_fr'.tr(),
    QuizDirectionChoice.both => 'stats.session_dir_both'.tr(),
  };

  // Localized short date (no intl dependency): month names come from the
  // active UI language and the {day}/{month} template lets each locale set its
  // own order (e.g. Korean "1월 5일", Japanese "1月5日").
  String _formatDate(DateTime d) {
    final months = 'date.months_short'.tr().split(',');
    return 'date.day_month'.tr(
      namedArgs: {'day': '${d.day}', 'month': months[d.month - 1]},
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = (session.accuracy * 100).round();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FrostedBox(
        borderRadius: BorderRadius.circular(14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Builder(
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final ink = isDark ? AppColors.onDark : AppColors.ink;
            final muted = _muted(ctx);
            // Small bold score: 4.5:1 on its card in both themes (V1-11).
            final Color scoreColor = pct >= 80
                ? (isDark ? AppColors.tealDark : AppColors.tealButton)
                : pct >= 50
                ? (isDark ? AppColors.clayDark : AppColors.clayText)
                : (isDark ? AppColors.roseDark : AppColors.roseText);
            return Row(
              children: [
                Icon(_modeIcon(session.mode), size: 18, color: AppColors.clay),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.listName,
                        style: AppTextStyles.fig(
                          14,
                          FontWeight.w600,
                        ).copyWith(color: ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_dirLabel(session.direction)} · ${formatCount(context, session.cardCount)} ${'stats.session_cards_unit'.tr()} · ${_formatDate(session.completedAt)}',
                        style: AppTextStyles.caption.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatPercent(context, pct),
                  style: AppTextStyles.fig(
                    16,
                    FontWeight.w800,
                  ).copyWith(color: scoreColor),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Secondary text in the theme on display: the light theme's muted is under
/// 4.5:1 on the dark ground (V1-11).
Color _muted(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppColors.onDarkMuted
    : AppColors.muted;
